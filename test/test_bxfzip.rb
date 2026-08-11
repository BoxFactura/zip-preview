require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
require 'securerandom'

class TestBxfzip < Minitest::Test
  def setup
    local_tmp = File.expand_path('../tmp', __dir__)
    FileUtils.mkdir_p(local_tmp)
    @test_dir = Dir.mktmpdir('bxfzip_test', local_tmp)
    @zip_file = File.join(@test_dir, 'test.zip')
    @bxfzip_bin = File.expand_path('../bin/bxfzip', __dir__)
  end

  def teardown
    # FileUtils.rm_rf(@test_dir)
  end

  def create_random_txt_file(dir, name)
    file_path = File.join(dir, "#{name}.txt")
    File.write(file_path, "#{name}: #{SecureRandom.hex(10)}")
    file_path
  end

  def count_files_in_zip(zip_file)
    output = `unzip -l #{zip_file}`
    # Count files (excluding directories and header/footer lines)
    output.lines.count { |line| line.match?(/^\s+\d+\s+\d{4}-\d{2}-\d{2}/) }
  end

  def test_create_append_and_delete_files
    # Create first batch directory with 10 files
    batch1_dir = File.join(@test_dir, 'batch1')
    Dir.mkdir(batch1_dir)

    # Using Rick and Morty (franchise #15)
    batch1_files = %w[rick morty summer beth jerry birdperson squanchy meeseeks unity pickle]
    batch1_files.each { |name| create_random_txt_file(batch1_dir, name) }

    # Zip first batch (should have 10 files)
    system("#{@bxfzip_bin} -z #{@zip_file} -p #{batch1_dir}")
    assert_equal 10, count_files_in_zip(@zip_file), "Expected 10 files after first zip"

    # Create second batch directory with 10 files
    batch2_dir = File.join(@test_dir, 'batch2')
    Dir.mkdir(batch2_dir)

    # Using more Rick and Morty characters
    batch2_files = %w[morty_jr snuffles scary_terry mr_poopybutthole noob_noob birdperson_jr gearhead revolio toxic_rick tiny_rick]
    batch2_files.each { |name| create_random_txt_file(batch2_dir, name) }

    # Append second batch (should have 20 files)
    system("#{@bxfzip_bin} -z #{@zip_file} -p #{batch2_dir}")
    assert_equal 20, count_files_in_zip(@zip_file), "Expected 20 files after appending second batch"

    # Create third batch directory with 10 files
    batch3_dir = File.join(@test_dir, 'batch3')
    Dir.mkdir(batch3_dir)

    # Even more Rick and Morty characters
    batch3_files = %w[cronenberg president_morty simple_rick tall_morty cop_rick cop_morty fascist_morty arthricia citadel_rick slow_rick]
    batch3_files.each { |name| create_random_txt_file(batch3_dir, name) }

    # Append third batch AND delete 3 files in one command
    files_to_delete = ['rick.txt', 'morty.txt', 'summer.txt']
    system("#{@bxfzip_bin} -z #{@zip_file} -p #{batch3_dir} -d #{files_to_delete.join(' ')}")

    # Should have 27 files (30 - 3)
    assert_equal 27, count_files_in_zip(@zip_file), "Expected 27 files after deleting 3 files"
  end
end
